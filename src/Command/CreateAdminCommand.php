<?php

namespace App\Command;

use App\Entity\User;
use App\Repository\UserRepository;
use Doctrine\ORM\EntityManagerInterface;
use Symfony\Component\Console\Attribute\AsCommand;
use Symfony\Component\Console\Command\Command;
use Symfony\Component\Console\Input\InputArgument;
use Symfony\Component\Console\Input\InputInterface;
use Symfony\Component\Console\Output\OutputInterface;
use Symfony\Component\Console\Style\SymfonyStyle;
use Symfony\Component\PasswordHasher\Hasher\UserPasswordHasherInterface;

/** Cria o primeiro administrador. Se o e-mail já existir, não faz nada. */
#[AsCommand(name: 'app:create-admin', description: 'Cria um usuário administrador')]
final class CreateAdminCommand extends Command
{
    public function __construct(
        private readonly UserRepository $users,
        private readonly UserPasswordHasherInterface $hasher,
        private readonly EntityManagerInterface $em,
    ) {
        parent::__construct();
    }

    protected function configure(): void
    {
        $this
            ->addArgument('email', InputArgument::REQUIRED, 'E-mail do administrador')
            ->addArgument('password', InputArgument::REQUIRED, 'Senha do administrador');
    }

    protected function execute(InputInterface $input, OutputInterface $output): int
    {
        $io = new SymfonyStyle($input, $output);
        $email = (string) $input->getArgument('email');

        if ($this->users->findOneByEmail($email)) {
            $io->note(sprintf('O administrador %s já existe.', $email));

            return Command::SUCCESS;
        }

        $admin = (new User())->setEmail($email)->setRoles([User::ROLE_ADMIN]);
        $admin->setPassword($this->hasher->hashPassword($admin, (string) $input->getArgument('password')));

        $this->em->persist($admin);
        $this->em->flush();

        $io->success(sprintf('Administrador %s criado.', $email));

        return Command::SUCCESS;
    }
}
