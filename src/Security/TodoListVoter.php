<?php

namespace App\Security;

use App\Entity\TodoList;
use App\Entity\User;
use Symfony\Component\Security\Core\Authentication\Token\TokenInterface;
use Symfony\Component\Security\Core\Authorization\Voter\Vote;
use Symfony\Component\Security\Core\Authorization\Voter\Voter;

/**
 * Quem pode fazer o quê numa lista:
 * - VIEW / EDIT (ver, mexer nas tarefas): dono ou quem recebeu a lista
 * - DELETE / SHARE (apagar, compartilhar): só o dono
 *
 * @extends Voter<string, TodoList>
 */
final class TodoListVoter extends Voter
{
    public const VIEW = 'LIST_VIEW';
    public const EDIT = 'LIST_EDIT';
    public const DELETE = 'LIST_DELETE';
    public const SHARE = 'LIST_SHARE';

    protected function supports(string $attribute, mixed $subject): bool
    {
        return $subject instanceof TodoList
            && in_array($attribute, [self::VIEW, self::EDIT, self::DELETE, self::SHARE], true);
    }

    protected function voteOnAttribute(string $attribute, mixed $subject, TokenInterface $token, ?Vote $vote = null): bool
    {
        $user = $token->getUser();
        if (!$user instanceof User) {
            return false;
        }

        return match ($attribute) {
            self::VIEW, self::EDIT => $subject->canBeAccessedBy($user),
            self::DELETE, self::SHARE => $subject->isOwnedBy($user),
            default => false,
        };
    }
}
