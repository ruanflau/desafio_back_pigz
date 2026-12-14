<?php

namespace App\Controller;

use App\Api\ApiPresenter;
use App\Dto\CreateTaskRequest;
use App\Dto\UpdateTaskRequest;
use App\Entity\Task;
use App\Entity\TodoList;
use App\Security\TodoListVoter;
use Doctrine\ORM\EntityManagerInterface;
use Symfony\Bridge\Doctrine\Attribute\MapEntity;
use Symfony\Component\HttpFoundation\JsonResponse;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\HttpKernel\Attribute\MapRequestPayload;
use Symfony\Component\HttpKernel\Exception\NotFoundHttpException;
use Symfony\Component\Routing\Attribute\Route;
use Symfony\Component\Security\Http\Attribute\IsGranted;

/**
 * Tarefas ficam dentro de uma lista. Dono e quem recebeu a lista podem
 * adicionar, concluir e remover (permissão LIST_EDIT do TodoListVoter).
 */
#[Route('/api/lists/{id}/tasks', requirements: ['id' => '\d+'])]
#[IsGranted(TodoListVoter::EDIT, subject: 'list')]
final class TaskController extends ApiController
{
    public function __construct(private readonly EntityManagerInterface $em)
    {
    }

    /** Adiciona uma tarefa na lista */
    #[Route('', name: 'api_tasks_create', methods: ['POST'])]
    public function create(
        #[MapEntity(id: 'id')] TodoList $list,
        #[MapRequestPayload] CreateTaskRequest $data,
    ): JsonResponse {
        $task = new Task(trim($data->title), $list);
        $this->em->persist($task);
        $this->em->flush();

        return $this->json(
            ApiPresenter::task($task),
            Response::HTTP_CREATED,
            ['Location' => $this->generateUrl('api_lists_show', ['id' => $list->getId()])],
        );
    }

    /** Conclui, reabre ou renomeia a tarefa */
    #[Route('/{taskId}', name: 'api_tasks_update', requirements: ['taskId' => '\d+'], methods: ['PATCH'])]
    public function update(
        #[MapEntity(id: 'id')] TodoList $list,
        #[MapEntity(id: 'taskId')] Task $task,
        #[MapRequestPayload] UpdateTaskRequest $data,
    ): JsonResponse {
        $this->assertTaskBelongsToList($task, $list);

        if (null !== $data->done) {
            $task->setDone($data->done);
        }
        if (null !== $data->title) {
            $task->setTitle(trim($data->title));
        }
        $this->em->flush();

        return $this->json(ApiPresenter::task($task));
    }

    /** Remove a tarefa */
    #[Route('/{taskId}', name: 'api_tasks_delete', requirements: ['taskId' => '\d+'], methods: ['DELETE'])]
    public function delete(
        #[MapEntity(id: 'id')] TodoList $list,
        #[MapEntity(id: 'taskId')] Task $task,
    ): Response {
        $this->assertTaskBelongsToList($task, $list);

        $list->removeTask($task);
        $this->em->flush();

        return new Response(null, Response::HTTP_NO_CONTENT);
    }

    /** Impede mexer numa tarefa de outra lista trocando só o id da lista na URL */
    private function assertTaskBelongsToList(Task $task, TodoList $list): void
    {
        if ($task->getList() !== $list) {
            throw new NotFoundHttpException();
        }
    }
}
